import AppKit

/// Server-Fenster: verbinden, blättern, laden. Die Gegenseite ist der Quell-Lister des Enhanced-Fensters.
final class EnServerWindow: EnToolWindow {
    private let saved = NSPopUpButton(), kind = NSPopUpButton(), host = NSTextField(), port = NSTextField(), user = NSTextField(), path = NSTextField()
    private let password = NSSecureTextField()
    private let tls = NSButton(checkboxWithTitle: "Verschlüsselt (FTPS)", target: nil, action: nil)
    private let hint = NSTextField(labelWithString: "")
    private var items: [EnRemoteItem] = [], dir = "", remote: EnRemote?, buttons: [NSButton] = [], working = false
    private var stop: NSButton!

    init(_ c: EnController) {
        super.init(c, title: "Server (SFTP und FTP)", columns: [("name", "Name", 420), ("size", "Größe", 110), ("date", "Geändert", 160)])
        kind.addItems(withTitles: ["SFTP", "FTP"]); kind.target = self; kind.action = #selector(kindChanged)
        saved.target = self; saved.action = #selector(pickSaved)
        for (f, ph, w) in [(host, "Server", 180.0), (port, "Port", 55), (user, "Benutzer", 120), (path, "Startordner", 200), (password, "Passwort (nicht gespeichert)", 190)] as [(NSTextField, String, Double)] {
            f.placeholderString = ph; f.widthAnchor.constraint(equalToConstant: w).isActive = true; f.setAccessibilityLabel(ph)
        }
        let connect = button("Verbinden", #selector(connectClicked)); connect.keyEquivalent = "\r"
        controls.addArrangedSubview(NSStackView(views: [saved, button("Merken", #selector(save)), button("Vergessen", #selector(forget))]))
        controls.addArrangedSubview(NSStackView(views: [kind, host, port, user, password]))
        controls.addArrangedSubview(NSStackView(views: [path, tls, connect]))
        hint.font = .systemFont(ofSize: 11); hint.textColor = .secondaryLabelColor; controls.addArrangedSubview(hint)
        footer.removeArrangedSubview(status); status.removeFromSuperview(); controls.addArrangedSubview(status)   // Fehler brauchen die ganze Breite
        buttons = [button("Hoch", #selector(up)), button("Herunterladen", #selector(download)), button("Hochladen", #selector(upload)),
                   button("Neuer Ordner", #selector(makeDir)), button("Umbenennen", #selector(rename)), button("Löschen", #selector(remove))]
        buttons.forEach { footer.addArrangedSubview($0) }
        stop = button("Abbrechen", #selector(cancel)); footer.addArrangedSubview(stop)
        table.target = self; table.doubleAction = #selector(open)
        reloadSaved(); kindChanged(); busy(false)
    }
    override func windowWillClose(_ n: Notification) { _ = next(); password.stringValue = ""; remote = nil; busy(false); items = []; table.reloadData() }

    private var server: EnServer {
        EnServer(name: "", kind: kind.indexOfSelectedItem == 1 ? "ftp" : "sftp", host: host.stringValue.trimmingCharacters(in: .whitespaces),
                 port: Int(port.stringValue) ?? 0, user: user.stringValue.trimmingCharacters(in: .whitespaces), path: path.stringValue, tls: kind.indexOfSelectedItem == 1 && tls.state == .on)
    }
    @objc private func kindChanged() {
        let ftp = kind.indexOfSelectedItem == 1
        password.isEnabled = ftp; tls.isEnabled = ftp
        password.placeholderString = ftp ? "Passwort (nicht gespeichert)" : "SSH-Schlüssel"
        hint.stringValue = ftp ? "FTP ohne Häkchen überträgt Passwort und Daten unverschlüsselt."
            : "SFTP meldet sich mit deinem SSH-Schlüssel an. Unbekannte Server zuerst einmal im Terminal verbinden."
    }
    private func reloadSaved() {
        saved.removeAllItems(); saved.addItem(withTitle: "Gespeicherte Server …"); saved.addItems(withTitles: c.settings.servers.map { $0.name })
    }
    @objc private func pickSaved() {
        let i = saved.indexOfSelectedItem - 1
        guard c.settings.servers.indices.contains(i) else { return }
        let s = c.settings.servers[i]
        kind.selectItem(at: s.kind == "ftp" ? 1 : 0); host.stringValue = s.host; port.stringValue = s.port > 0 ? String(s.port) : ""
        user.stringValue = s.user; path.stringValue = s.path; tls.state = s.tls ? .on : .off; password.stringValue = ""; kindChanged()
    }
    @objc private func save() {
        var s = server
        guard !s.host.isEmpty else { return }
        s.name = (s.user.isEmpty ? "" : s.user + "@") + s.host + " (\(s.kind.uppercased()))"
        c.settings.servers.removeAll { $0.name == s.name }; c.settings.servers.append(s); c.save(); reloadSaved(); saved.selectItem(withTitle: s.name)
    }
    @objc private func forget() {
        let i = saved.indexOfSelectedItem - 1
        guard c.settings.servers.indices.contains(i) else { return }
        c.settings.servers.remove(at: i); c.save(); reloadSaved()
    }

    private func busy(_ on: Bool) {
        working = on; stop?.isEnabled = on
        buttons.forEach { $0.isEnabled = !on && remote != nil }
    }
    /// Serverarbeit im Hintergrund, danach neu auflisten.
    private func work(_ text: String, _ job: @escaping (inout EnRemote, (String) -> Void) throws -> Void, list newDir: String? = nil) {
        guard !working, var r = remote else { return }
        let g = next(), target = newDir ?? dir
        busy(true); status.stringValue = text
        r.cancelled = { [weak self] in self?.current() != g }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var failure: String?, listing: (dir: String, items: [EnRemoteItem])?
            do { try job(&r) { name in DispatchQueue.main.async { if self?.current() == g { self?.status.stringValue = "\(text) \(name)" } } } }
            catch { failure = error.localizedDescription }
            do { listing = try r.list(target) } catch { failure = failure ?? error.localizedDescription }
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.c.refreshAll()
                guard self.current() == g else { return }
                if let l = listing { self.dir = l.dir; self.items = l.items; self.table.reloadData() }
                self.busy(false)
                let count = "\(self.items.count) Objekte in \(self.dir.isEmpty ? "(Anmeldeordner)" : self.dir)"
                self.status.stringValue = failure.map { "Fehler: " + $0.replacingOccurrences(of: "\n", with: " · ") } ?? count
                self.status.toolTip = self.status.stringValue
            }
        }
    }
    @objc private func connectClicked() {
        guard !working else { return }
        remote = EnRemote(server: server, password: password.stringValue); items = []; dir = ""; table.reloadData()
        work("Verbinde …", { _, _ in }, list: server.path)
    }
    @objc private func cancel() { _ = next(); busy(false); status.stringValue = "Abgebrochen" }
    private var selected: [EnRemoteItem] { table.selectedRowIndexes.filter { $0 < items.count }.map { items[$0] } }
    @objc private func open() {
        let r = table.clickedRow
        guard r >= 0, r < items.count, items[r].isDir else { return }
        work("Öffne …", { _, _ in }, list: EnRemote.join(dir, items[r].name))
    }
    @objc private func up() {
        var parent = (dir as NSString).deletingLastPathComponent
        if dir == "/" { parent = "/" }
        work("Öffne …", { _, _ in }, list: parent)
    }
    @objc private func download() {
        let list = selected, from = dir, to = c.panes[c.source].url
        guard !list.isEmpty else { status.stringValue = "Nichts markiert"; return }
        guard !EnArchive.contains(to) else { status.stringValue = "In ein Archiv kann nicht geschrieben werden"; return }
        work("Lade", { r, progress in for i in list { try r.download(i, in: from, to: to, progress: progress) } })
    }
    @objc private func upload() {
        let files = c.panes[c.source].selection.map { $0.url }, to = dir
        guard !files.isEmpty else { status.stringValue = "Im Quell-Lister ist nichts markiert"; return }
        let existing = files.map { $0.lastPathComponent }.filter { n in items.contains { $0.name == n } }
        if !existing.isEmpty && !confirm("Auf dem Server schon vorhanden", existing.prefix(8).joined(separator: ", ") + " – gleichnamige Dateien werden endgültig ersetzt.", "Ersetzen") { return }
        work("Sende", { r, progress in for f in files { try r.upload(f, to: to, progress: progress) } })
    }
    private func ask(_ title: String, _ value: String) -> String? {
        let a = NSAlert(); a.messageText = title
        let f = NSTextField(frame: NSRect(x: 0, y: 0, width: 300, height: 24)); f.stringValue = value; a.accessoryView = f
        a.addButton(withTitle: "OK"); a.addButton(withTitle: "Abbrechen"); a.window.initialFirstResponder = f
        guard a.runModal() == .alertFirstButtonReturn, EnRemote.safeName(f.stringValue) else { return nil }
        return f.stringValue
    }
    @objc private func makeDir() {
        guard let n = ask("Neuer Ordner auf dem Server", "") else { return }
        let p = EnRemote.join(dir, n)
        work("Lege an …", { r, _ in try r.makeDir(p) })
    }
    @objc private func rename() {
        guard let i = selected.first, let n = ask("Neuer Name", i.name), n != i.name else { return }
        guard !items.contains(where: { $0.name == n }) else { status.stringValue = "„\(n)“ gibt es schon"; return }
        let a = EnRemote.join(dir, i.name), b = EnRemote.join(dir, n)
        work("Benenne um …", { r, _ in try r.rename(a, b) })
    }
    @objc private func remove() {
        let list = selected, from = dir
        guard !list.isEmpty, confirm("\(list.count) Objekte auf dem Server löschen?", "Endgültig, samt Inhalt der Ordner. Auf dem Server gibt es keinen Papierkorb: " + list.prefix(8).map { $0.name }.joined(separator: ", "), "Endgültig löschen") else { return }
        work("Lösche", { r, progress in for i in list { try r.delete(i, in: from, progress: progress) } })
    }
    override func numberOfRows(in t: NSTableView) -> Int { items.count }
    override func tableView(_ t: NSTableView, viewFor col: NSTableColumn?, row: Int) -> NSView? {
        let i = items[row]
        switch col!.identifier.rawValue {
        case "name": return cell((i.isDir ? "📁 " : "") + i.name)
        case "size": return cell(i.isDir ? "—" : ByteCountFormatter.string(fromByteCount: Int64(i.size), countStyle: .file))
        default: return cell(i.date, .secondaryLabelColor)
        }
    }
}
