import AppKit
import ImageIO
import PDFKit

// Metadatenbereich und unterer Werkzeugbereich (Suche, Protokoll, Rückgängig).

enum EnMeta {
    static func rows(_ u: URL) -> [(String, String)] {
        let v = try? u.resourceValues(forKeys: [.localizedTypeDescriptionKey, .fileSizeKey, .creationDateKey, .contentModificationDateKey, .isDirectoryKey])
        var r: [(String, String)] = [("Name", u.lastPathComponent), ("Art", v?.localizedTypeDescription ?? "")]
        if v?.isDirectory != true { r.append(("Größe", ByteCountFormatter.string(fromByteCount: Int64(v?.fileSize ?? 0), countStyle: .file))) }
        if let d = v?.creationDate { r.append(("Erstellt", EnPane.df.string(from: d))) }
        if let d = v?.contentModificationDate { r.append(("Geändert", EnPane.df.string(from: d))) }
        if let p = (try? FileManager.default.attributesOfItem(atPath: u.path))?[.posixPermissions] as? Int { r.append(("Rechte", String(p, radix: 8))) }
        if let s = CGImageSourceCreateWithURL(u as CFURL, nil), let m = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any],
           let w = m[kCGImagePropertyPixelWidth] as? Int, let h = m[kCGImagePropertyPixelHeight] as? Int {
            r.append(("Maße", "\(w) × \(h)"))
            let tiff = m[kCGImagePropertyTIFFDictionary] as? [CFString: Any], exif = m[kCGImagePropertyExifDictionary] as? [CFString: Any]
            if let c = tiff?[kCGImagePropertyTIFFModel] as? String { r.append(("Kamera", c)) }
            if let d = exif?[kCGImagePropertyExifDateTimeOriginal] as? String { r.append(("Aufgenommen", d)) }
            if let f = exif?[kCGImagePropertyExifFNumber] as? Double { r.append(("Blende", "f/\(f)")) }
        }
        if u.pathExtension.lowercased() == "pdf", let d = PDFDocument(url: u) { r.append(("Seiten", "\(d.pageCount)")) }
        if let item = MDItemCreateWithURL(nil, u as CFURL), let s = MDItemCopyAttribute(item, kMDItemDurationSeconds) as? Double {
            r.append(("Dauer", String(format: "%d:%02d", Int(s) / 60, Int(s) % 60)))
        }
        return r
    }
    static func tags(_ u: URL) -> [String] { (try? URL(fileURLWithPath: u.path).resourceValues(forKeys: [.tagNamesKey]))?.tagNames ?? [] }
    static func setTags(_ t: [String], _ u: URL) throws { try (u as NSURL).setResourceValue(t, forKey: .tagNamesKey) }

    /// Namenssuche unterhalb von `root`; mit * oder ? als Muster, sonst Teilwort. Höchstens `limit` Treffer.
    static func search(_ root: URL, _ query: String, hidden: Bool, limit: Int = 500, cancelled: () -> Bool = { false }) -> [URL] {
        let q = query.contains("*") || query.contains("?") ? query : "*\(query)*"
        var out: [URL] = []
        guard !query.isEmpty, let e = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil, options: hidden ? [] : [.skipsHiddenFiles]) else { return [] }
        let pred = NSPredicate(format: "SELF LIKE[cd] %@", q)
        while let u = e.nextObject() as? URL {
            if cancelled() || out.count >= limit { break }
            if pred.evaluate(with: u.lastPathComponent) { out.append(u) }
        }
        return out
    }
}

final class EnUtility: NSView, NSTableViewDataSource, NSTableViewDelegate {
    unowned let c: EnController
    let mode = NSSegmentedControl(labels: ["Suchen", "Protokoll", "Rückgängig", "Aufträge"], trackingMode: .selectOne, target: nil, action: nil)
    private let field = NSSearchField(), table = NSTableView(), note = NSTextField(labelWithString: "")
    private var hits: [URL] = []
    var log: [String] = []
    private var generation = 0
    private let lock = NSLock()

    init(_ c: EnController) {
        self.c = c
        super.init(frame: .zero)
        wantsLayer = true
        mode.selectedSegment = 0; mode.target = self; mode.action = #selector(switched)
        field.placeholderString = "Suchen im Quellordner (Return), z. B. *.pdf"; field.target = self; field.action = #selector(startSearch)
        field.sendsSearchStringImmediately = false; field.sendsWholeSearchString = true
        field.widthAnchor.constraint(equalToConstant: 300).isActive = true
        note.font = .systemFont(ofSize: 11)
        let close = NSButton(title: "×", target: self, action: #selector(closePanel)); close.bezelStyle = .recessed
        for b in [pause, NSButton(title: "Abbrechen", target: self, action: #selector(cancelSelected)), NSButton(title: "Alle abbrechen", target: self, action: #selector(cancelAll))] {
            b.bezelStyle = .rounded; b.controlSize = .small; jobButtons.addArrangedSubview(b)
        }
        let head = NSStackView(views: [mode, field, note, jobButtons, NSView(), close]); head.edgeInsets = NSEdgeInsets(top: 4, left: 8, bottom: 0, right: 8)
        let col = NSTableColumn(identifier: .init("t")); col.width = 900; table.addTableColumn(col); table.headerView = nil
        table.dataSource = self; table.delegate = self; table.target = self; table.doubleAction = #selector(openRow)
        let sc = NSScrollView(); sc.documentView = table; sc.hasVerticalScroller = true; sc.hasHorizontalScroller = true; sc.autohidesScrollers = true
        let v = NSStackView(views: [head, sc]); v.orientation = .vertical; v.alignment = .leading; v.spacing = 4
        v.translatesAutoresizingMaskIntoConstraints = false; addSubview(v)
        NSLayoutConstraint.activate([v.topAnchor.constraint(equalTo: topAnchor), v.bottomAnchor.constraint(equalTo: bottomAnchor),
            v.leadingAnchor.constraint(equalTo: leadingAnchor), v.trailingAnchor.constraint(equalTo: trailingAnchor),
            head.widthAnchor.constraint(equalTo: v.widthAnchor), sc.widthAnchor.constraint(equalTo: v.widthAnchor)])
    }
    required init?(coder: NSCoder) { fatalError() }

    func apply() {
        layer?.backgroundColor = c.settings.color("panel").cgColor
        table.backgroundColor = c.settings.color("bg"); note.textColor = c.settings.color("panelText")
        mode.selectedSegment = min(3, max(0, c.settings.utilityTab)); reload()
    }
    func reload() {
        let jobs = mode.selectedSegment == 3
        field.isHidden = mode.selectedSegment != 0; note.isHidden = mode.selectedSegment != 0; jobButtons.isHidden = !jobs
        pause.title = EnJobs.paused ? "Fortsetzen" : "Pause"
        let sel = table.selectedRowIndexes
        table.reloadData(); table.selectRowIndexes(sel, byExtendingSelection: false)
    }
    func show(_ segment: Int) { mode.selectedSegment = segment; switched() }
    private let jobButtons = NSStackView()
    private lazy var pause = NSButton(title: "Pause", target: self, action: #selector(pauseJobs))
    @objc private func pauseJobs() { c.run("PauseJobs") }
    /// Markierte Aufträge, ohne Markierung der laufende.
    @objc private func cancelSelected() {
        let jobs = table.selectedRowIndexes.filter { $0 < EnJobs.list.count }.map { EnJobs.list[$0] }
        if jobs.isEmpty { EnJobs.cancelCurrent() } else { jobs.forEach { $0.cancel() } }
        reload()
    }
    @objc private func cancelAll() { c.run("CancelAllJobs"); reload() }
    func focusSearch() { mode.selectedSegment = 0; c.settings.utilityTab = 0; reload(); window?.makeFirstResponder(field) }
    func add(_ line: String) {
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
        log.insert(f.string(from: Date()) + "  " + line, at: 0)
        if log.count > 500 { log.removeLast() }
        reload()
    }
    @objc private func switched() { c.settings.utilityTab = mode.selectedSegment; c.save(); reload() }
    @objc private func closePanel() { c.run("ToggleUtility") }
    private func current() -> Int { lock.lock(); defer { lock.unlock() }; return generation }
    @objc private func startSearch() {
        lock.lock(); generation += 1; let g = generation; lock.unlock()
        let root = c.panes[c.source].url, q = field.stringValue, hidden = c.settings.showHidden
        hits = []; table.reloadData(); note.stringValue = q.isEmpty ? "" : "Suche läuft …"
        DispatchQueue.global(qos: .userInitiated).async {
            let r = EnMeta.search(root, q, hidden: hidden, cancelled: { self.current() != g })
            DispatchQueue.main.async {
                guard self.current() == g else { return }
                self.hits = r; self.note.stringValue = q.isEmpty ? "" : "\(r.count) Treffer" + (r.count >= 500 ? " (erste 500)" : ""); self.table.reloadData()
            }
        }
    }
    private var lines: [String] {
        switch mode.selectedSegment {
        case 0: return hits.map { $0.path }
        case 1: return log
        case 3: return EnJobs.lines
        default: return c.undoDescriptions
        }
    }
    func numberOfRows(in t: NSTableView) -> Int { lines.count }
    func tableView(_ t: NSTableView, viewFor col: NSTableColumn?, row: Int) -> NSView? {
        let l = NSTextField(labelWithString: lines[row]); l.textColor = c.settings.color("text"); l.lineBreakMode = .byTruncatingMiddle; return l
    }
    /// Doppelklick auf einen Treffer: im Quell-Lister dorthin springen und markieren.
    @objc private func openRow() {
        let r = table.clickedRow
        guard mode.selectedSegment == 0, r >= 0, r < hits.count else { return }
        let p = c.panes[c.source]
        p.go(hits[r].deletingLastPathComponent()); p.select(hits[r])
    }
}
