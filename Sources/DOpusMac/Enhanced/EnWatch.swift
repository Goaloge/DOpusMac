import AppKit

// Ordner-Überwachung: Was neu in einem Ordner landet, wird nach Regeln verschoben, kopiert, umbenannt oder an einen Kurzbefehl gegeben.
// Bewusst vorsichtig: vorhandene Dateien bleiben unberührt, nichts wird überschrieben, es gibt keine Löschregel.

struct EnWatchRule: Codable, Equatable {
    enum Action: Int, Codable, CaseIterable {
        case move, copy, rename, shortcut
        var title: String { ["Verschieben nach", "Kopieren nach", "Umbenennen (Muster)", "Kurzbefehl ausführen"][rawValue] }
    }
    var id = UUID().uuidString
    var folder = "", pattern = ""           // Muster wie *.pdf;rechnung*, leer = alles
    var action = Action.move, target = ""   // Zielordner, Namensmuster oder Name des Kurzbefehls
    var on = true

    static func path(_ s: String) -> String { URL(fileURLWithPath: (s as NSString).expandingTildeInPath).standardizedFileURL.resolvingSymlinksInPath().path }
    func matches(_ name: String) -> Bool { EnSelectRule(pattern: pattern).matches(name: name, isDir: false, size: 0, date: Date()) }

    /// Warum die Regel so nicht geht; nil = in Ordnung. Ketten zwischen überwachten Ordnern sind ausgeschlossen, sonst liefen Dateien im Kreis.
    func problem(others: [EnWatchRule]) -> String? {
        var dir: ObjCBool = false
        if folder.isEmpty || !FileManager.default.fileExists(atPath: EnWatchRule.path(folder), isDirectory: &dir) || !dir.boolValue { return "Den überwachten Ordner gibt es nicht" }
        if target.trimmingCharacters(in: .whitespaces).isEmpty { return "Ziel, Muster oder Kurzbefehl fehlt" }
        if action == .shortcut && target.hasPrefix("-") { return "Ungültiger Name des Kurzbefehls" }
        if action == .rename && (target.contains("/") || !target.contains("{")) { return "Das Muster braucht einen Platzhalter wie {name} und darf keinen Schrägstrich enthalten" }
        if action == .move || action == .copy {
            let to = EnWatchRule.path(target)
            if !FileManager.default.fileExists(atPath: to, isDirectory: &dir) || !dir.boolValue { return "Den Zielordner gibt es nicht" }
            if (others + [self]).contains(where: { EnWatchRule.path($0.folder) == to }) { return "Das Ziel wird selbst überwacht" }
        }
        let me = EnWatchRule.path(folder)
        if others.contains(where: { ($0.action == .move || $0.action == .copy) && EnWatchRule.path($0.target) == me }) { return "Dieser Ordner ist Ziel einer anderen Regel" }
        return nil
    }
}

final class EnWatcher {
    static let shared = EnWatcher(file: EnStore.dir.appendingPathComponent("ueberwachung.json"))
    private let file: URL
    private(set) var rules: [EnWatchRule] = []
    private(set) var log: [String] = []
    var changed: () -> Void = {}
    var runShortcut: (String, URL) -> Void = { _, _ in }
    var enabled: () -> Bool = { EnSwitch.automation.on }
    private var known: [String: Set<String>] = [:]                      // je Regel: schon da gewesen oder erledigt
    private var pending: [String: [String: String]] = [:]              // je Regel: noch im Entstehen (Name → Größe und Zeit)
    private var timer: Timer?

    init(file: URL) {
        self.file = file
        if let d = try? Data(contentsOf: file), let r = try? JSONDecoder().decode([EnWatchRule].self, from: d) { rules = r }
        runShortcut = { [weak self] name, url in
            let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts"); p.arguments = ["run", name, "-i", url.path]
            p.terminationHandler = { p in if p.terminationStatus != 0 { DispatchQueue.main.async { self?.note("Kurzbefehl „\(name)“ ist fehlgeschlagen: \(url.lastPathComponent)") } } }
            do { try p.run() } catch { self?.note("Kurzbefehl „\(name)“ ließ sich nicht starten") }
        }
        rules.forEach { _ = scan($0) }          // Bestand merken, bevor etwas Neues kommt
    }
    func start() {
        timer?.invalidate(); timer = nil
        guard enabled(), rules.contains(where: { $0.on }) else { return }
        // Was während der Pause dazukam, bleibt liegen
        known = [:]; pending = [:]; rules.forEach { _ = scan($0) }
        let t = Timer(timeInterval: 3, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common); timer = t
    }
    func set(_ new: [EnWatchRule]) {
        let old = rules; rules = new
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(rules).write(to: file, options: .atomic)
        // Neue, geänderte und wieder eingeschaltete Regeln fangen beim heutigen Bestand an
        for r in rules where old.first(where: { $0.id == r.id }) != r { known[r.id] = nil; pending[r.id] = nil; _ = scan(r) }
        start(); changed()
    }
    private func note(_ s: String) {
        let df = DateFormatter(); df.dateFormat = "HH:mm:ss"
        log.append(df.string(from: Date()) + "  " + s); if log.count > 200 { log.removeFirst() }
        changed()
    }
    /// Dateien im Ordner mit Größe und Zeit; nil, wenn er nicht lesbar ist (Laufwerk weg). Dann bleibt der gemerkte Stand.
    private func scan(_ r: EnWatchRule) -> [String: String]? {
        let dir = URL(fileURLWithPath: EnWatchRule.path(r.folder))
        guard r.on, let list = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey], options: [.skipsHiddenFiles]) else { return nil }
        var out: [String: String] = [:]
        for u in list {
            // Halbfertige Downloads in Ruhe lassen
            if ["crdownload", "download", "part", "partial", "tmp"].contains(u.pathExtension.lowercased()) { continue }
            guard let v = try? u.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]), v.isRegularFile == true else { continue }
            out[u.lastPathComponent] = "\(v.fileSize ?? 0) \(v.contentModificationDate?.timeIntervalSince1970 ?? 0)"
        }
        if known[r.id] == nil { known[r.id] = Set(out.keys) }
        return out
    }
    func tick() {
        guard enabled() else { return }
        var did = false
        for r in rules where r.on {
            guard let now = scan(r) else { continue }
            var seen = known[r.id, default: []].intersection(now.keys), wait: [String: String] = [:]
            for (name, state) in now.sorted(by: { $0.key < $1.key }) where !seen.contains(name) {
                // Erst anfassen, wenn sich Größe und Zeit seit dem letzten Blick nicht mehr ändern
                if pending[r.id]?[name] != state { wait[name] = state; continue }
                seen.insert(name)
                if r.matches(name) { if let renamed = apply(r, name) { seen.insert(renamed) }; did = true }
            }
            known[r.id] = seen; pending[r.id] = wait
        }
        if did { EnController.all.forEach { $0.refresh() } }
    }
    /// Gibt beim Umbenennen den neuen Namen zurück, damit er nicht noch einmal als neu gilt.
    private func apply(_ r: EnWatchRule, _ name: String) -> String? {
        let fm = FileManager.default, from = URL(fileURLWithPath: EnWatchRule.path(r.folder)).appendingPathComponent(name)
        if let p = r.problem(others: rules.filter { $0.id != r.id && $0.on }) { note("\(name): \(p)"); return nil }
        do {
            switch r.action {
            case .move, .copy:
                let to = EnOps.freeName(URL(fileURLWithPath: EnWatchRule.path(r.target)).appendingPathComponent(name))
                if r.action == .move { try fm.moveItem(at: from, to: to) } else { try fm.copyItem(at: from, to: to) }
                note("\(name) \(r.action == .move ? "verschoben" : "kopiert") → \(to.path)")
            case .rename:
                var rule = EnRenameRule(); rule.template = r.target
                guard let item = EnRename.preview([from], rule).first else { return nil }
                if let p = item.problem, p != "Existiert schon" { note("\(name): nicht umbenannt (\(p))"); return nil }
                guard item.changed else { return nil }
                let to = EnOps.freeName(from.deletingLastPathComponent().appendingPathComponent(item.newName))
                try fm.moveItem(at: from, to: to)
                note("\(name) umbenannt in \(to.lastPathComponent)")
                return to.lastPathComponent
            case .shortcut:
                runShortcut(r.target, from)
                note("\(name) an Kurzbefehl „\(r.target)“ gegeben")
            }
        } catch { note("\(name): \(error.localizedDescription)") }
        return nil
    }
}

final class EnWatchWindow: EnToolWindow {
    private let folder = NSTextField(), pattern = NSTextField(), target = NSTextField()
    private let action = NSPopUpButton()
    private let history = NSTextField(wrappingLabelWithString: "")
    private var choose: NSButton!
    private let master = NSButton(checkboxWithTitle: EnSwitch.automation.title, target: nil, action: nil)
    private var watcher: EnWatcher { EnWatcher.shared }

    init(_ c: EnController) {
        super.init(c, title: "Ordner-Überwachung", columns: [("on", "Aktiv", 50), ("folder", "Überwachter Ordner", 250), ("pattern", "Dateien", 110), ("action", "Aktion", 150), ("target", "Ziel", 220)])
        action.addItems(withTitles: EnWatchRule.Action.allCases.map { $0.title }); action.target = self; action.action = #selector(actionChanged)
        for (f, ph, w) in [(folder, "Überwachter Ordner", 360.0), (pattern, "Dateien, z. B. *.pdf;rechnung* (leer = alle)", 280), (target, "", 360)] as [(NSTextField, String, Double)] {
            f.placeholderString = ph; f.setAccessibilityLabel(ph.isEmpty ? "Ziel" : ph); f.widthAnchor.constraint(equalToConstant: w).isActive = true
        }
        folder.stringValue = c.panes[c.source].url.path
        choose = button("Wählen …", #selector(pickTarget))
        master.target = self; master.action = #selector(switched); master.state = EnSwitch.automation.on ? .on : .off
        controls.addArrangedSubview(master)
        controls.addArrangedSubview(NSStackView(views: [folder, button("Wählen …", #selector(pickFolder)), pattern]))
        controls.addArrangedSubview(NSStackView(views: [action, target, choose, button("Regel hinzufügen", #selector(add))]))
        controls.addArrangedSubview(label("Gilt nur für Dateien, die ab jetzt dazukommen, und nur solange DOpusMac läuft. Nichts wird überschrieben."))
        history.font = .systemFont(ofSize: 11); history.textColor = .secondaryLabelColor; history.maximumNumberOfLines = 4
        controls.addArrangedSubview(history)
        footer.addArrangedSubview(button("An/Aus", #selector(toggle))); footer.addArrangedSubview(button("Regel entfernen", #selector(removeRule)))
        watcher.changed = { [weak self] in self?.reload() }
        actionChanged(); reload()
    }
    private func reload() {
        table.reloadData()
        history.stringValue = watcher.log.suffix(4).joined(separator: "\n")
    }
    @objc private func switched() {
        let on = EnSwitch.automation.ask(master.state == .on)
        master.state = on ? .on : .off; status.stringValue = on ? "Automatisierung läuft" : "Automatisierung ist aus"
    }
    @objc private func actionChanged() {
        let a = EnWatchRule.Action(rawValue: action.indexOfSelectedItem)!
        target.placeholderString = ["Zielordner", "Zielordner", "Muster, z. B. {date} {name}", "Name des Kurzbefehls"][a.rawValue]
        choose.isHidden = a == .rename || a == .shortcut
        if a == .move || a == .copy { target.stringValue = c.dest.url.path } else { target.stringValue = "" }
    }
    private func pick() -> String? {
        let p = NSOpenPanel(); p.canChooseDirectories = true; p.canChooseFiles = false; p.canCreateDirectories = true
        return p.runModal() == .OK ? p.url?.path : nil
    }
    @objc private func pickFolder() { if let p = pick() { folder.stringValue = p } }
    @objc private func pickTarget() { if let p = pick() { target.stringValue = p } }
    @objc private func add() {
        let r = EnWatchRule(folder: folder.stringValue, pattern: pattern.stringValue, action: EnWatchRule.Action(rawValue: action.indexOfSelectedItem)!, target: target.stringValue)
        if let p = r.problem(others: watcher.rules) { status.stringValue = p; return }
        watcher.set(watcher.rules + [r]); status.stringValue = EnSwitch.automation.on ? "Regel angelegt" : "Regel angelegt – oben noch die Automatisierung erlauben"
    }
    @objc private func toggle() {
        var r = watcher.rules
        for i in table.selectedRowIndexes where i < r.count {
            r[i].on.toggle()
            if r[i].on, let p = r[i].problem(others: r.enumerated().filter { $0.offset != i }.map { $0.element }) { status.stringValue = p; return }
        }
        watcher.set(r)
    }
    @objc private func removeRule() {
        var r = watcher.rules
        for i in table.selectedRowIndexes.reversed() where i < r.count { r.remove(at: i) }
        watcher.set(r)
    }
    override func numberOfRows(in t: NSTableView) -> Int { watcher.rules.count }
    override func tableView(_ t: NSTableView, viewFor col: NSTableColumn?, row: Int) -> NSView? {
        let r = watcher.rules[row]
        let text: String
        switch col!.identifier.rawValue {
        case "on": text = r.on ? "✓" : "—"
        case "folder": text = (r.folder as NSString).abbreviatingWithTildeInPath
        case "pattern": text = r.pattern.isEmpty ? "alle" : r.pattern
        case "action": text = r.action.title
        default: text = (r.target as NSString).abbreviatingWithTildeInPath
        }
        return cell(text, r.on ? .labelColor : .secondaryLabelColor)
    }
}
